//
//  ClosureTests.swift
//  Harmonize
//
//  Copyright (c) Perry Street Software 2024. All Rights Reserved.
//

import Foundation
import HarmonizeSemantics
import XCTest
import SwiftSyntax

final class ClosuresTests: XCTestCase {
    private var sourceSyntax = """
    public final class Klass {
        private var name: String = ""
    
        public func call() {
            execute { param in self.name.doSomething(param) }
    
            execute { [weak self] param in
                var foo: Int = 0
                self.name.doSomething(param)
            }
    
            execute { [unowned self] param in self.name.doSomething(param) }
    
            executeWithReturnValue { param -> Bool in param.contains("true") }
        }

        public func callWithArguments() {
            publisher
                .handleEvents(
                    receiveOutput: { output in self.name = output },
                    receiveCompletion: { [weak self] completion in self?.finish(completion) }
                )
                .sink { value in print(value) }

            execute(1, action: { argument in nested(action: { inner in print(inner) }) })

            animate { animation in print(animation) } completion: { finished in print(finished) }

            execute(1, action: finish)
        }

        public func callWithSelfInArgument() {
            execute(action: { self.finish() })
        }

        public func callWithNestedCalls() {
            publisher
                .map { callInChainedClosure() }
                .handleEvents(receiveOutput: { nested(action: { callInArgument() }) })
                .sink { callInTrailingClosure() } receiveValue: { callInAdditionalClosure() }
        }
    }
    """.parsed()
    
    private lazy var visitor = {
        DeclarationsCollector(
            sourceCodeLocation: SourceCodeLocation(
                sourceFilePath: nil,
                sourceFileTree: sourceSyntax
            )
        )
    }()
    
    override func setUp() {
        visitor.walk(sourceSyntax)
    }
    
    func testParsesClosures() throws {
        let function = visitor.classes.first!.functions.first!
        XCTAssertTrue(function.functionCalls.allSatisfy(\.isClosure))
    }
    
    func testParsesClosuresParameters() throws {
        let function = visitor.classes.first!.functions.first!
        XCTAssertEqual(
            ["param", "param", "param", "param"],
            function.functionCalls.compactMap(\.closure).flatMap(\.parameters)
        )
    }

    func testParsesClosuresVariables() throws {
        let function = visitor.classes.first!.functions.first!
        XCTAssertEqual(
            ["foo"],
            function.functionCalls.compactMap(\.closure).flatMap(\.variables).map(\.name)
        )
    }

    func testParsesClosuresReturnClause() throws {
        let function = visitor.classes.first!.functions.first!
        XCTAssertEqual(
            [String(describing: Bool.self)],
            function.functionCalls
                .compactMap { $0.closure?.returnClause?.typeAnnotation?.annotation }
        )
    }
    
    func testParsesIfClosuresHasSelfReferences() throws {
        let function = visitor.classes.first!.functions.first!
        XCTAssertTrue(
            function.functionCalls[0...2].allSatisfy { $0.closure?.hasSelfReference ?? false }
        )
    }
    
    func testParsesCaptures() throws {
        let function = visitor.classes.first!.functions.first!
        let closures = function.functionCalls.compactMap(\.closure)
        
        let capturesSelf = closures.contains { $0.isCapturing(valueOf: "self") }
        let capturesWeakSelf = closures.contains { $0.isCapturingWeak(valueOf: "self") }
        let capturesUnownedSelf = closures.contains { $0.isCapturingUnowned(valueOf: "self") }
        
        XCTAssertTrue(capturesSelf && capturesWeakSelf && capturesUnownedSelf)
    }

    func testClosuresIncludesClosuresPassedAsArguments() throws {
        let function = visitor.classes.first!.functions[1]
        XCTAssertEqual(
            ["output", "completion", "value", "argument", "animation", "finished"],
            function.closures().flatMap(\.parameters)
        )
    }

    func testClosuresByNameIncludesClosuresPassedAsArguments() throws {
        let function = visitor.classes.first!.functions[1]
        XCTAssertEqual(["argument"], function.closures(named: "execute").flatMap(\.parameters))
        XCTAssertEqual(["inner"], function.closures(named: "nested").flatMap(\.parameters))
    }

    func testClosuresByNameIncludesClosuresOfChainedCalls() throws {
        let functions = visitor.classes.first!.functions
        XCTAssertEqual(
            ["output", "completion"],
            functions[1].closures(named: "handleEvents").flatMap(\.parameters)
        )
        XCTAssertEqual(["value"], functions[1].closures(named: "sink").flatMap(\.parameters))
        XCTAssertEqual(1, functions[3].closures(named: "nested").count)
    }

    func testFindsSelfReferenceInClosurePassedAsArgument() throws {
        let function = visitor.classes.first!.functions[2]
        XCTAssertTrue(function.hasAnyClosureWithSelfReference)
    }

    func testInvokesIncludingClosuresFindsCallsInEveryClosure() throws {
        let function = visitor.classes.first!.functions[3]
        XCTAssertTrue(function.invokes("callInArgument", includeClosures: true))
        XCTAssertTrue(function.invokes("callInChainedClosure", includeClosures: true))
        XCTAssertTrue(function.invokes("callInTrailingClosure", includeClosures: true))
        XCTAssertTrue(function.invokes("callInAdditionalClosure", includeClosures: true))
        XCTAssertFalse(function.invokes("callInArgument"))
    }
}
